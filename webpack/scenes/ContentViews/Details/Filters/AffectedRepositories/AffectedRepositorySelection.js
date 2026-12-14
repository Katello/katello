import React, { useState, useMemo } from 'react';
import { shallowEqual, useSelector, useDispatch } from 'react-redux';
import PropTypes from 'prop-types';
import { SimpleSelect } from '@patternfly/react-templates';
import { translate as __ } from 'foremanReact/common/I18n';
import { selectCVFilterDetails } from '../../ContentViewDetailSelectors';
import { editCVFilter, getCVFilterDetails } from '../../ContentViewDetailActions';

const AffectedRepositorySelection = ({
  cvId, filterId, setShowAffectedRepos, disabled,
}) => {
  const dispatch = useDispatch();
  const response = useSelector(state => selectCVFilterDetails(state, cvId, filterId), shallowEqual);
  const { repositories = [] } = response;
  const [type, setType] = useState(repositories.length ? 'affect_repos' : 'all_repos');

  const onSelect = (event, selection) => {
    if (selection === 'all_repos') {
      setShowAffectedRepos(false);
      if (repositories.length) {
        dispatch(editCVFilter(
          filterId,
          { id: filterId, repository_ids: [] },
          () => {
            dispatch(getCVFilterDetails(cvId, filterId));
          },
        ));
      }
    }
    if (selection === 'affect_repos') {
      setShowAffectedRepos(true);
    }
    setType(selection);
  };

  const typeOptions = useMemo(() => [
    { value: 'all_repos', content: __('Apply to all repositories in the CV'), selected: type === 'all_repos' },
    { value: 'affect_repos', content: __('Apply to subset of repositories'), selected: type === 'affect_repos' },
  ], [type]);

  return (
    <SimpleSelect
      initialOptions={typeOptions}
      onSelect={onSelect}
      toggleWidth="auto"
      toggleProps={{ ouiaId: 'affected-repos', id: 'affected_repos', 'aria-label': 'affected_repos' }}
      isDisabled={disabled}
    />
  );
};

AffectedRepositorySelection.propTypes = {
  cvId: PropTypes.oneOfType([PropTypes.string, PropTypes.number]).isRequired,
  filterId: PropTypes.oneOfType([PropTypes.string, PropTypes.number]).isRequired,
  setShowAffectedRepos: PropTypes.func.isRequired,
  disabled: PropTypes.bool,
};

AffectedRepositorySelection.defaultProps = {
  disabled: false,
};
export default AffectedRepositorySelection;
