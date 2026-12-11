import React, { useEffect } from 'react';
import { useSelector, useDispatch } from 'react-redux';
import {
  Content,
  ContentVariants,
} from '@patternfly/react-core';
import { STATUS } from 'foremanReact/constants';
import PropTypes from 'prop-types';
import { selectContentDetails, selectContentDetailsStatus } from '../ContentSelectors';
import contentConfig from '../ContentConfig';
import { getContentDetails } from '../ContentActions';
import Loading from '../../../components/Loading';
/* eslint-disable react/no-array-index-key */
const ContentInfo = ({ contentType, id, tabKey }) => {
  const dispatch = useDispatch();
  const detailsResponse = useSelector(selectContentDetails);
  const detailsStatus = useSelector(selectContentDetailsStatus);

  const config = contentConfig.find(type => type.names.pluralLabel === contentType);
  const { columnHeaders } = config.tabs.find(header => header.tabKey === tabKey);

  useEffect(() => {
    if (!detailsResponse) {
      dispatch(getContentDetails(contentType, id));
    }
  });

  if (detailsStatus === STATUS.PENDING) {
    return <Loading />;
  }

  return (
    <Content className="margin-0-24">
      <Content component={ContentVariants.dl}>
        {columnHeaders.map((col, index) => [
          <Content
            key={`${index}_${col.title}`}
            component={ContentVariants.dt}
          > {col.title}
          </Content>,
          <Content
            key={index}
            component={ContentVariants.dd}
          > {col.getProperty(detailsResponse)}
          </Content>])}
      </Content>
    </Content>
  );
};

export default ContentInfo;

ContentInfo.propTypes = {
  contentType: PropTypes.string.isRequired,
  id: PropTypes.number.isRequired,
  tabKey: PropTypes.string.isRequired,
};
