/* eslint-disable react/no-array-index-key */
import React, { useState } from 'react';
import { translate as __ } from 'foremanReact/common/I18n';
import PropTypes from 'prop-types';
import { kebabCase } from 'lodash';
import {
  shallowEqual,
  useSelector,
} from 'react-redux';
import { SimpleSelect } from '@patternfly/react-templates';
import {
  TableVariant,
  Tbody,
  Td,
  Th,
  Thead,
  Tr,
} from '@patternfly/react-table';
import { useUrlParams } from 'foremanReact/components/PF/TableIndexPage/Table/TableHooks';
import TableWrapper from '../../../../../components/Table/TableWrapper';
import { TableType } from './ContentViewVersionDetailConfig';

const ContentViewVersionDetailsTable = ({
  tableConfig: {
    name,
    repoType,
    responseSelector,
    statusSelector,
    autocompleteEndpoint,
    autocompleteQueryParams,
    bookmarkController,
    fetchItems,
    columnHeaders,
    hideSearch,
    route,
  }, repositories,
}) => {
  const ALL_REPOSITORIES = __('All Repositories');
  const [searchQuery, updateSearchQuery] = useState('');
  const { repository_id: urlParamId } = useUrlParams();

  const relevantRepositories = repositories
    .filter(({ content_type: contentType }) => repoType === contentType);

  const selectedList = relevantRepositories.length > 1 ? [
    {
      id: undefined,
      name: ALL_REPOSITORIES,
    },
    ...relevantRepositories] :
    relevantRepositories;

  const presetIndex = selectedList
    .findIndex(({ library_instance_id: id }) =>
      id === Number(urlParamId));
  const [selected, setSelected] = useState(presetIndex === -1 ? 0 : presetIndex);

  const response = useSelector(responseSelector, shallowEqual);
  const { results, ...metadata } = response;
  const status = useSelector(statusSelector, shallowEqual);

  const fetchItemsWithRepositoryId = (params) => {
    if (selectedList?.length === 1) return fetchItems(params);
    return fetchItems({ repository_id: selectedList[selected]?.id, ...params });
  };

  return (
    <div>
      <TableWrapper
        {...{
          metadata,
          searchQuery,
          updateSearchQuery,
          status,
          autocompleteEndpoint,
          autocompleteQueryParams,
          bookmarkController,
          hideSearch,
        }}
        ouiaId={`content-view-version-details-${kebabCase(route)}-table`}
        additionalListeners={[selected]}
        fetchItems={fetchItemsWithRepositoryId}
        emptySearchTitle={__('Your search returned no matching ') + name}
        emptySearchBody={__('Try changing your search criteria.')}
        emptyContentTitle={__('No matching ') + name + __(' found.')}
        emptyContentBody=""
        variant={TableVariant.compact}
        actionButtons={
          repoType &&
          <SimpleSelect
            toggleProps={{ ouiaId: 'repo-type-selector' }}
            onSelect={(_e, selection) => {
              const index = selectedList
                .findIndex((({ name: repoName }) => repoName === selection));
              setSelected(index || 0);
            }}
            initialOptions={selectedList.map(({ name: repoName }, index) => ({
              value: repoName,
              content: repoName,
              isDisabled: selectedList.length === 1,
              selected: index === selected,
            }))}
          />
        }
      >
        <Thead>
          <Tr ouiaId="column-headers">
            {columnHeaders.map(({ title, width }) =>
              <Th width={width} key={`${title}-header`}>{title}</Th>)}
          </Tr>
        </Thead>
        <Tbody>
          {results?.map((result, index) => (
            <Tr key={`column-${index}`} ouiaId={`column-${index}`}>
              {columnHeaders.map(({ getProperty }, colIndex) =>
                <Td key={`cell-${colIndex}`}>{getProperty(result)} </Td>)}
            </Tr>
          ))}
        </Tbody>
      </TableWrapper >
    </div >
  );
};

ContentViewVersionDetailsTable.propTypes = {
  tableConfig: TableType.isRequired,
  repositories: PropTypes.arrayOf(PropTypes.shape({
    id: PropTypes.number,
    name: PropTypes.string,
    content_type: PropTypes.string,
    label: PropTypes.string,
    library_instance_id: PropTypes.number,
  })).isRequired,
};

export default ContentViewVersionDetailsTable;
